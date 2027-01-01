require "etl"

module Api
  module V1
    class EventsController < ::Api::V1::BaseController
      include BackgroundNotifiable

      before_action :set_event, except: [:index, :create]
      before_action :authorize_event, except: [:index, :create]

      # GET /api/v1/events/:id
      def show
        if prepared_params[:include]&.include?("efforts")
          ActiveRecord::Associations::Preloader.new(records: [@event], associations: { efforts: :person }).call
        end
        serialize_and_render(@event)
      end

      # POST /api/v1/events
      def create
        event = Event.new(permitted_params)
        authorize event

        if event.save
          event.reload
          serialize_and_render(event, status: :created)
        else
          render_errors(event)
        end
      end

      # PUT /api/v1/events/:id
      def update
        if update_with_authorization(@event, permitted_params)
          serialize_and_render(@event)
        else
          render_errors(@event)
        end
      end

      # DELETE /api/v1/events/:id
      def destroy
        if @event.destroy
          serialize_and_render(@event)
        else
          render_errors(@event)
        end
      end

      # GET /api/v1/events/:id/spread
      def spread
        params[:display_style] ||= "absolute"
        presenter = ::EventSpreadDisplay.new(event: @event, params: prepared_params)
        serialize_and_render(presenter, include: :effort_times_rows, serializer: ::Api::V1::EventSpreadSerializer)
      end

      def import
        importer = ::Etl::ImporterFromContext.build(@event, params, current_user)
        importer.import
        errors = importer.errors + importer.invalid_records.map { |record| jsonapi_error_object(record) }

        if errors.present?
          render json: { errors: errors }, status: :unprocessable_content
        else
          ::Etl::EventImportProcess.perform!(@event, importer)
          render json: {}, status: :created
        end
      end

      private

      def set_event
        @event = find_viewable(Event)
      end

      def authorize_event
        authorize @event
      end
    end
  end
end
